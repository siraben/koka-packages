import kktest/assert
import kktest/runner
import kktest/prop
import hashmap/map

// ----------------------------------------------------------------------------
// Reference implementation: an association list.  Every property below is
// stated against this, so a bug in the tree shows up as a disagreement with
// something obviously correct rather than as a self-consistent wrong answer.
// ----------------------------------------------------------------------------

alias ref-map = list<(int, int)>

fun ref-insert( m : ref-map, k : int, v : int ) : ref-map
  m.filter(fn(kv) kv.fst != k) ++ [(k, v)]

fun ref-remove( m : ref-map, k : int ) : ref-map
  m.filter(fn(kv) kv.fst != k)

fun ref-lookup( m : ref-map, k : int ) : maybe<int>
  match m.filter(fn(kv) kv.fst == k)
    Cons(kv, _) -> Just(kv.snd)
    Nil         -> Nothing

// ----------------------------------------------------------------------------
// A key whose hash collides on purpose, so collision handling is exercised
// rather than assumed.
// ----------------------------------------------------------------------------

struct clashing
  tag : int

fun clashing/hash( c : clashing ) : int
  c.tag % 3        // three buckets for everything

fun clashing/(==)( a : clashing, b : clashing ) : bool
  a.tag == b.tag

fun clashing/show( c : clashing ) : string
  "C" ++ c.tag.show

fun int/hash( i : int ) : int
  i

fun mi( m : maybe<int> ) : string
  match m
    Just(x) -> "Just(" ++ x.show ++ ")"
    Nothing -> "Nothing"

// A sequence of operations applied to both implementations must agree.
fun ops-agree( ops : list<(int, int)> ) : div bool
  val built  = ops.foldl(map/empty(), fn(m, o) m.insert(o.fst, o.snd))
  val refbuilt = ops.foldl([], fn(m : ref-map, o) ref-insert(m, o.fst, o.snd))
  built.size == refbuilt.length &&
    refbuilt.all(fn(kv) built.lookup(kv.fst) == Just(kv.snd)) &&
    built.list.all(fn(kv) ref-lookup(refbuilt, kv.fst) == Just(kv.snd)) &&
    built.is-balanced && built.is-ordered

fun insert-then-lookup( xs : list<int> ) : div bool
  val m = xs.foldl(map/empty(), fn(acc, x) acc.insert(x, x * 2))
  xs.all(fn(x) m.lookup(x) == Just(x * 2))

fun remove-all-empties( xs : list<int> ) : div bool
  val m  = xs.foldl(map/empty(), fn(acc, x) acc.insert(x, x))
  val m2 = xs.foldl(m, fn(acc, x) acc.remove(x))
  m2.size == 0 && m2.is-balanced

fun stays-balanced( xs : list<int> ) : div bool
  val m = xs.foldl(map/empty(), fn(acc, x) acc.insert(x, x))
  m.is-balanced && m.is-ordered

// The same property under a hash that puts everything in three buckets, so the
// entry count and the node count are as far apart as this key type can push
// them.  Under the identity hash the two are equal and the property is much
// weaker than it looks.
fun clashing-stays-balanced( xs : list<int> ) : div bool
  val m  = xs.foldl(map/empty(), fn(acc, x) acc.insert(Clashing(x), x))
  val m2 = xs.foldl(m, fn(acc, x) if x % 2 == 0 then acc.remove(Clashing(x)) else acc)
  m.is-balanced && m.is-ordered && m2.is-balanced && m2.is-ordered

// Entry-wise reference versions bypass split/join. Compare complete ordered
// associations, not map equality (which would miss a reordered bucket).
fun algebra-agrees( xs : list<int>, ys : list<int>, ?hash : int -> int ) : div bool
  val a = xs.foldl(map/empty(), fn(m, k) m.insert(k, 2 * k + 1))
  val b = ys.foldl(map/empty(), fn(m, k) m.insert(k, 3 * k - 7))
  val before-a = a.list
  val before-b = b.list
  val combine = fn(x : int, y : int) x - y
  val plain-union = a.union(b)
  val u = a.union-with(b, combine)
  val i = a.intersection-with(b, combine)
  val d = a.difference(b)
  val ref-union = before-b.foldl(a, fn(m, kv) m.insert-with(kv.fst, kv.snd, combine))
  val ref-intersection = before-a.foldl(map/empty(), fn(m, kv) {
    match b.lookup(kv.fst)
      Nothing -> m
      Just(right) -> m.insert(kv.fst, combine(kv.snd, right))
  })
  val ref-difference = before-a.filter(fn(kv) !b.contains(kv.fst))
  plain-union.list == before-b.foldl(a, fn(m, kv) m.insert-with(kv.fst, kv.snd, fn(l, _r) l)).list &&
    u.list == ref-union.list && i.list == ref-intersection.list && d.list == ref-difference &&
    [plain-union, u, i, d].all(fn(m) m.is-balanced && m.is-ordered) &&
    a.list == before-a && b.list == before-b

struct labelled-key
  tag : int
  label : string

fun labelled-key/hash( k : labelled-key ) : int
  if k.tag < 100 then 0 else k.tag

fun labelled-key/(==)( a : labelled-key, b : labelled-key ) : bool
  a.tag == b.tag

fun main()
  run-tests([
    group("basics", [
      test("empty", fn()
        val m : hmap<int,int> = map/empty()
        assert-equal(m.size, 0)
        assert-true(m.is-empty)
        assert-equal(mi(m.lookup(1)), "Nothing")
      ),
      test("insert and lookup", fn()
        val m = map/empty().insert(1, 10).insert(2, 20)
        assert-equal(m.size, 2)
        assert-equal(mi(m.lookup(1)), "Just(10)")
        assert-equal(mi(m.lookup(2)), "Just(20)")
        assert-equal(mi(m.lookup(3)), "Nothing")
      ),
      test("duplicate keys replace, they do not accumulate", fn()
        val m = map/empty().insert(1, 10).insert(1, 99)
        assert-equal(m.size, 1)
        assert-equal(mi(m.lookup(1)), "Just(99)")
      ),
      test("insert-with combines", fn()
        val m = map/empty().insert(1, 10).insert-with(1, 5, fn(old : int, new : int) old + new)
        assert-equal(mi(m.lookup(1)), "Just(15)")
      ),
      test("update only touches present keys", fn()
        val m = map/empty().insert(1, 10)
        assert-equal(mi(m.update(1, fn(v) v + 1).lookup(1)), "Just(11)")
        assert-equal(m.update(2, fn(v) v + 1).size, 1)
      ),
      test("alter can insert, replace, and remove", fn()
        val inserted = map/empty().alter(1, fn(_old) Just(10))
        val replaced = inserted.alter(1, fn(old) {
          match old
            Just(v) -> Just(v + 5)
            Nothing -> Nothing
        })
        val removed = replaced.alter(1, fn(_old) Nothing)
        assert-equal(mi(inserted.lookup(1)), "Just(10)")
        assert-equal(mi(replaced.lookup(1)), "Just(15)")
        assert-true(removed.is-empty)
      ),
      test("get with a default", fn()
        val m = map/empty().insert(1, 10)
        assert-equal(m.get(1, -1), 10)
        assert-equal(m.get(2, -1), -1)
      ),
    ]),

    group("removal", [
      test("removes", fn()
        val m = map/empty().insert(1, 10).insert(2, 20).remove(1)
        assert-equal(m.size, 1)
        assert-equal(mi(m.lookup(1)), "Nothing")
        assert-equal(mi(m.lookup(2)), "Just(20)")
      ),
      test("removing an absent key is a no-op", fn()
        val m = map/empty().insert(1, 10)
        assert-equal(m.remove(99).size, 1)
      ),
      test("removing from empty is a no-op", fn()
        val m : hmap<int,int> = map/empty()
        assert-equal(m.remove(1).size, 0)
      ),
      test("pop returns the value and remaining map", fn()
        val m = map/hmap([(1,10), (2,20)])
        match m.pop(1)
          Nothing -> assert-true(False, "present key did not pop")
          Just((v, rest)) ->
            assert-equal(v, 10)
            assert-equal(rest.size, 1)
            assert-equal(mi(rest.lookup(1)), "Nothing")
        assert-true(m.pop(99).is-nothing)
      ),
      test("remove every key in a large map", fn()
        val ks = list(1, 300)
        val m  = ks.foldl(map/empty(), fn(acc, k) acc.insert(k, k))
        val m2 = ks.foldl(m, fn(acc, k) acc.remove(k))
        assert-equal(m2.size, 0)
        assert-true(m2.is-balanced)
      ),
    ]),

    group("collisions", [
      test("distinct keys with the same hash all survive", fn()
        val m = [1,2,3,4,5,6].foldl(map/empty(), fn(acc, i) acc.insert(Clashing(i), i * 10))
        assert-equal(m.size, 6)
        assert-equal(mi(m.lookup(Clashing(4))), "Just(40)")
        assert-equal(mi(m.lookup(Clashing(7))), "Nothing")
      ),
      // Nothing pinned the documented within-bucket order, which is how the
      // module header came to state the opposite of what the code does.
      test("within one bucket, insertion order is preserved", fn()
        // 1, 4 and 7 all hash to 1, so these three share a bucket
        val m = [1,4,7].foldl(map/empty(), fn(acc, i) acc.insert(Clashing(i), i))
        assert-equal(m.values.show, [1,4,7].show)
      ),
      test("removal from a bucket keeps the others", fn()
        val m = [1,2,3,4].foldl(map/empty(), fn(acc, i) acc.insert(Clashing(i), i))
        val m2 = m.remove(Clashing(1))
        assert-equal(m2.size, 3)
        assert-equal(mi(m2.lookup(Clashing(1))), "Nothing")
        assert-equal(mi(m2.lookup(Clashing(4))), "Just(4)")
      ),
      test("replacing inside a bucket does not grow it", fn()
        val m = [1,4].foldl(map/empty(), fn(acc, i) acc.insert(Clashing(i), i))
        val m2 = m.insert(Clashing(4), 99)
        assert-equal(m2.size, 2)
        assert-equal(mi(m2.lookup(Clashing(4))), "Just(99)")
      ),
      // Every other `is-balanced` assertion in this file runs under the
      // identity hash, where each bucket holds exactly one entry and the entry
      // count and the node count coincide.  These two run where they do not:
      // an entry can only leave a bucket by being removed, so a balancer that
      // weighed buckets by their length would be stating an invariant no
      // rotation can restore.
      test("a heavier bucket than its sibling stays balanced", fn()
        // C(3) and C(6) both hash to 0 and share a bucket; C(1) hashes to 1
        val m = [1,3,6].foldl(map/empty(), fn(acc, i) acc.insert(Clashing(i), i))
        assert-equal(m.size, 3)
        assert-true(m.is-balanced, "tree is not weight balanced")
        assert-true(m.is-ordered, "node hashes are not strictly increasing")
      ),
      test("ten entries in one bucket and one in each of the others", fn()
        val ks = list(1, 10).map(fn(i) i * 3) ++ [1, 2]
        val m  = ks.foldl(map/empty(), fn(acc, i) acc.insert(Clashing(i), i))
        assert-equal(m.size, 12)
        assert-true(m.is-balanced, "tree is not weight balanced")
        assert-true(m.is-ordered, "node hashes are not strictly increasing")
      ),
    ]),

    group("iteration and conversion", [
      test("list round trips", fn()
        val m = map/hmap([(1,10), (2,20), (3,30)])
        assert-equal(m.size, 3)
        assert-equal(m.keys.length, 3)
        assert-equal(m.values.length, 3)
      ),
      test("iteration order is ascending hash", fn()
        // with hash = identity for ints, that is ascending key order
        val m = map/hmap([(3,30), (1,10), (2,20)])
        assert-equal(m.keys.show, [1,2,3].show)
      ),
      test("map over values", fn()
        val m = map/hmap([(1,10), (2,20)]).map(fn(v) v + 1)
        assert-equal(mi(m.lookup(1)), "Just(11)")
        assert-equal(mi(m.lookup(2)), "Just(21)")
      ),
      test("map-with-key can use both fields", fn()
        val m = map/hmap([(1,10), (2,20)]).map-with-key(fn(k, v) k + v)
        assert-equal(mi(m.lookup(1)), "Just(11)")
        assert-equal(mi(m.lookup(2)), "Just(22)")
      ),
      test("filter", fn()
        val m = map/hmap([(1,10), (2,20), (3,30)]).filter(fn(_k, v) v > 15)
        assert-equal(m.size, 2)
        assert-equal(mi(m.lookup(1)), "Nothing")
      ),
      test("filter-map transforms and drops in one pass", fn()
        val m = map/hmap([(1,10), (2,20), (3,30)]).filter-map(fn(k, v) {
          if k % 2 == 0 then Just(v / 10) else Nothing
        })
        assert-equal(m.size, 1)
        assert-equal(mi(m.lookup(2)), "Just(2)")
      ),
      test("foreach visits every entry", fn()
        var total := 0
        map/hmap([(1,10), (2,20)]).foreach(fn(_k, v) total := total + v)
        assert-equal(total, 30)
      ),
      test("fold visits in iteration order without allocating a list", fn()
        val rendered = map/hmap([(3,30), (1,10), (2,20)])
                          .fold("", fn(acc, k, _v) acc ++ k.show)
        assert-equal(rendered, "123")
      ),
    ]),

    group("combining", [
      test("union is left biased", fn()
        val a = map/hmap([(1,10), (2,20)])
        val b = map/hmap([(2,200), (3,300)])
        val u = a.union(b)
        assert-equal(u.size, 3)
        assert-equal(mi(u.lookup(2)), "Just(20)")
      ),
      test("union-with combines overlaps", fn()
        val u = map/hmap([(1,10), (2,20)])
                   .union-with(map/hmap([(2,3), (3,4)]),
                               fn(a : int, b : int) a + b)
        assert-equal(mi(u.lookup(1)), "Just(10)")
        assert-equal(mi(u.lookup(2)), "Just(23)")
        assert-equal(mi(u.lookup(3)), "Just(4)")
      ),
      test("intersection and difference", fn()
        val a = map/hmap([(1,10), (2,20), (3,30)])
        val b = map/hmap([(2,200), (3,300), (4,400)])
        val i = a.intersect(b)
        val d = a.difference(b)
        assert-equal(i.keys.show, [2,3].show)
        assert-equal(mi(i.lookup(2)), "Just(20)")
        assert-equal(d.keys.show, [1].show)
      ),
      test("intersection-with supports different value types", fn()
        val a = map/hmap([(1,10), (2,20)])
        val b = map/hmap([(2,"x"), (3,"y")])
        val i = a.intersection-with(b, fn(n : int, s : string) n.show ++ s)
        match i.lookup(2)
          Just(v) -> assert-equal(v, "20x")
          Nothing -> assert-true(False, "overlap was lost")
      ),
    ]),

    group("structural algebra", [
      test("disjoint ordered and interleaved hashes, and skewed overlap in both directions", fn()
        val xs = list(-512, -1)
        val ys = list(0, 511).reverse
        val small = [-256, -128, 256]
        assert-true(algebra-agrees(xs, ys))
        assert-true(algebra-agrees(ys, xs))
        assert-true(algebra-agrees(xs.map(fn(x) 2 * x), xs.map(fn(x) 2 * x + 1)))
        assert-true(algebra-agrees(xs, small))
        assert-true(algebra-agrees(small, xs))
        assert-true(algebra-agrees(xs, []))
        assert-true(algebra-agrees([], xs))
        assert-true(algebra-agrees(xs, xs.reverse))
      ),
      test("union and intersection retain left representatives and collision order", fn()
        val a = map/hmap([(Labelled-key(7, "a7"), 70), (Labelled-key(1, "a1"), 10), (Labelled-key(4, "a4"), 40)])
        val b = map/hmap([(Labelled-key(1, "b1"), 2), (Labelled-key(10, "b10"), 3),
                          (Labelled-key(7, "b7"), 1), (Labelled-key(3, "b3"), 9)])
        val u = a.union-with(b, fn(l, r) l - r)
        val i = a.intersection-with(b, fn(l, r) (l, r))
        val d = a.difference(b)
        assert-equal(u.keys.map(fn(k) k.label), ["a7", "a1", "a4", "b10", "b3"])
        assert-equal(u.values, [69, 8, 40, 3, 9])
        assert-equal(i.keys.map(fn(k) k.label), ["a7", "a1"])
        assert-equal(i.values, [(70, 1), (10, 2)])
        assert-equal(d.keys.map(fn(k) k.label), ["a4"])
        val folded = u.fold([], fn(acc, k, _v) Cons(k.label, acc)).reverse
        assert-equal(folded, u.keys.map(fn(k) k.label))
        assert-equal(a.values, [70, 10, 40])
        assert-equal(b.values, [2, 3, 1, 9])

        // The right tree now supplies the pivot, but not the key representative.
        val wide = a.insert(Labelled-key(100, "a100"), 100).insert(Labelled-key(101, "a101"), 101)
        assert-equal(wide.union(b).keys.map(fn(k) k.label),
                     ["a7", "a1", "a4", "b10", "b3", "a100", "a101"])
        assert-equal(wide.intersect(b).keys.map(fn(k) k.label), ["a7", "a1"])
      ),
      test("large signed hashes retain their full ordering", fn()
        val wide = fn(x : int) x * 18446744073709551616
        assert-true(algebra-agrees([-2, 0, 2, -1], [3, -2, -3, 2], ?hash = wide))
      ),
      test("deletion after split and join leaves source versions intact", fn()
        val a = list(-256, 255).foldl(map/empty(), fn(m, k) m.insert(k, k))
        val b = list(-250, 250).reverse.foldl(map/empty(), fn(m, k) m.insert(k * 2, k))
        val u = a.union(b)
        val i = a.intersect(b)
        val d = u.difference(i)
        val removed = d.keys.foldl(d, fn(m, k) m.remove(k))
        assert-true(removed.is-empty)
        assert-true(d.is-balanced && d.is-ordered)
        assert-true(d.list == u.list.filter(fn(kv) !i.contains(kv.fst)))
        assert-true(a.keys == list(-256, 255))
        assert-true(b.keys == list(-250, 250).map(fn(k) k * 2))
      ),
    ]),

    group("equality", [
      test("same contents, different insertion order", fn()
        val a = map/hmap([(1,10), (2,20), (3,30)])
        val b = map/hmap([(3,30), (1,10), (2,20)])
        assert-true(a == b)
      ),
      test("different values", fn()
        assert-false(map/hmap([(1,10)]) == map/hmap([(1,11)]))
      ),
      test("different sizes", fn()
        assert-false(map/hmap([(1,10)]) == map/hmap([(1,10), (2,20)]))
      ),
      test("empty equals empty", fn()
        val a : hmap<int,int> = map/empty()
        val b : hmap<int,int> = map/empty()
        assert-true(a == b)
      ),
    ]),

    group("invariants", [
      test("balanced and ordered after many inserts", fn()
        val m = list(1, 500).foldl(map/empty(), fn(acc, i) acc.insert(i, i))
        assert-equal(m.size, 500)
        assert-true(m.is-balanced, "tree is not weight balanced")
        assert-true(m.is-ordered, "node hashes are not strictly increasing")
      ),
      test("balanced after inserts in descending order", fn()
        val m = list(1, 500).reverse.foldl(map/empty(), fn(acc, i) acc.insert(i, i))
        assert-true(m.is-balanced)
        assert-true(m.is-ordered)
      ),
      test("balanced after interleaved insert and remove", fn()
        var m := map/empty()
        var i := 0
        while { i < 400 }
          m := m.insert(i, i)
          if i % 3 == 0 && i > 0 then m := m.remove(i - 1)
          i := i + 1
        assert-true(m.is-balanced)
        assert-true(m.is-ordered)
      ),
    ]),

    group("properties", [
      test("insert then lookup", fn()
        check(gen-list(gen-int(0, 200)), insert-then-lookup)
      ),
      test("removing everything empties the map", fn()
        check(gen-list(gen-int(0, 200)), remove-all-empties)
      ),
      test("stays balanced and ordered", fn()
        check(gen-list(gen-int(-500, 500)), stays-balanced)
      ),
      test("stays balanced and ordered under a colliding hash", fn()
        check(gen-list(gen-int(0, 200)), clashing-stays-balanced)
      ),
      test("agrees with an association-list reference", fn()
        check(gen-list(gen-pair(gen-int(0, 50), gen-int())), ops-agree)
      ),
      test("algebra matches entry-wise reference with distinct and colliding hashes", fn()
        val keys = gen-list(gen-int(-100, 100))
        check(gen-pair(keys, keys), fn(p) {
          algebra-agrees(p.fst, p.snd) &&
            algebra-agrees(p.fst, p.snd, ?hash = fn(k) k / 4) &&
            algebra-agrees(p.fst, p.snd, ?hash = fn(k) k % 3)
        }, runs = 400, max-size = 100)
      ),
    ]),
  ])
