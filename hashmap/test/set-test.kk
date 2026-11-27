import kktest/assert
import kktest/runner
import kktest/prop
import hashmap/set

fun int/hash( i : int ) : int
  i

// insertion sort: small inputs only, and it keeps the test free of
// assumptions about what the standard library provides
fun isort( xs : list<int> ) : div list<int>
  xs.foldl([], fn(acc, x) insert-sorted(acc, x))

fun insert-sorted( xs : list<int>, x : int ) : div list<int>
  match xs
    Nil -> [x]
    Cons(y, rest) -> if x <= y then Cons(x, xs) else Cons(y, insert-sorted(rest, x))

fun sorted( s : hset<int> ) : div string
  s.list.isort.show

fun dedup( xs : list<int> ) : div list<int>
  xs.foldl([], fn(acc, x) if acc.any(fn(y) y == x) then acc else Cons(x, acc))

// set laws, checked against list operations
// Stated against sorted lists rather than the library's own `(==)`: phrased in
// terms of `union`/`intersect`/`(==)` alone, a broken `(==)` that always
// returned True satisfied all of these.
fun union-is-commutative( p : (list<int>, list<int>) ) : div bool
  sorted(union(hset(p.fst), hset(p.snd))) == sorted(union(hset(p.snd), hset(p.fst))) &&
    sorted(union(hset(p.fst), hset(p.snd))) == (p.fst ++ p.snd).dedup.isort.show

fun intersect-is-commutative( p : (list<int>, list<int>) ) : div bool
  sorted(intersect(hset(p.fst), hset(p.snd))) == sorted(intersect(hset(p.snd), hset(p.fst))) &&
    sorted(intersect(hset(p.fst), hset(p.snd)))
      == p.fst.filter(fn(x) p.snd.any(fn(y) x == y)).dedup.isort.show

fun difference-removes( p : (list<int>, list<int>) ) : div bool
  val d = difference(hset(p.fst), hset(p.snd))
  d.list.all(fn(x) !hset(p.snd).member(x)) &&
    p.fst.all(fn(x) hset(p.snd).member(x) || d.member(x))

fun union-is-a-superset( p : (list<int>, list<int>) ) : div bool
  val u = union(hset(p.fst), hset(p.snd))
  subset(hset(p.fst), u) && subset(hset(p.snd), u) &&
    // and independently of `subset`, which is also the library's
    (p.fst ++ p.snd).all(fn(x) u.list.any(fn(y) x == y))

fun no-duplicates( xs : list<int> ) : div bool
  hset(xs).size == xs.foldl([], fn(acc : list<int>, x) if acc.any(fn(y) y == x) then acc else Cons(x, acc)).length

fun main()
  run-tests([
    group("basics", [
      test("empty", fn()
        val s : hset<int> = set/empty()
        assert-equal(s.size, 0)
        assert-true(s.is-empty)
        assert-false(s.is-notempty)
        assert-false(s.member(1))
      ),
      test("insert and member", fn()
        val s = set/empty().insert(1).insert(2)
        assert-equal(s.size, 2)
        assert-true(s.is-notempty)
        assert-true(s.member(1))
        assert-true(s.contains(1))
        assert-false(s.member(3))
      ),
      test("singleton", fn()
        val s = singleton(7)
        assert-equal(s.size, 1)
        assert-true(s.member(7))
      ),
      test("inserting twice does not grow the set", fn()
        assert-equal(set/empty().insert(1).insert(1).size, 1)
      ),
      test("remove", fn()
        val s = hset([1,2,3]).remove(2)
        assert-equal(s.size, 2)
        assert-false(s.member(2))
      ),
      test("removing an absent element is a no-op", fn()
        assert-equal(hset([1]).remove(9).size, 1)
      ),
    ]),

    group("operations", [
      test("union", fn()
        assert-equal(sorted(union(hset([1,2]), hset([2,3]))), [1,2,3].show)
      ),
      test("intersect", fn()
        assert-equal(sorted(intersect(hset([1,2,3]), hset([2,3,4]))), [2,3].show)
      ),
      test("difference", fn()
        assert-equal(sorted(difference(hset([1,2,3]), hset([2]))), [1,3].show)
      ),
      test("symmetric difference", fn()
        assert-equal(sorted(symmetric-difference(hset([1,2,3]), hset([2,3,4]))),
                     [1,4].show)
      ),
      test("algebra preserves order within shared collision buckets", fn()
        val collide = fn(_ : int) 0
        val a = hset([7, 1, 4], ?hash = collide)
        val b = hset([1, 10, 7, 3], ?hash = collide)
        assert-equal(a.union(b, ?hash = collide).list, [7, 1, 4, 10, 3])
        assert-equal(a.intersect(b, ?hash = collide).list, [7, 1])
        assert-equal(a.difference(b, ?hash = collide).list, [4])
        assert-equal(a.symmetric-difference(b, ?hash = collide).list, [4, 10, 3])
        assert-equal(a.list, [7, 1, 4])
        assert-equal(b.list, [1, 10, 7, 3])
      ),
      test("subset", fn()
        assert-true(subset(hset([1,2]), hset([1,2,3])))
        assert-false(subset(hset([1,4]), hset([1,2,3])))
        assert-true(subset(set/empty(), hset([1])))
      ),
      test("proper subset, superset, and disjoint", fn()
        assert-true(proper-subset(hset([1,2]), hset([1,2,3])))
        assert-false(proper-subset(hset([1,2]), hset([1,2])))
        assert-true(superset(hset([1,2,3]), hset([1,2])))
        assert-true(disjoint(hset([1,2]), hset([3,4])))
        assert-false(disjoint(hset([1,2]), hset([2,3])))
      ),
      test("filter, map, fold, and foreach", fn()
        val evens = hset([1,2,3,4]).filter(fn(x) x % 2 == 0)
        assert-equal(sorted(evens), [2,4].show)
        assert-equal(sorted(evens.map(fn(x) x * 10)), [20,40].show)
        assert-equal(evens.fold(0, fn(total, x) total + x), 6)
        var total := 0
        evens.foreach(fn(x) total := total + x)
        assert-equal(total, 6)
      ),
      test("equality ignores insertion order", fn()
        assert-true(set/(==)(hset([1,2,3]), hset([3,1,2])))
        assert-false(set/(==)(hset([1,2]), hset([1,2,3])))
      ),
    ]),

    group("properties", [
      test("union is commutative", fn()
        check(gen-pair(gen-list(gen-int(0,50)), gen-list(gen-int(0,50))), union-is-commutative)
      ),
      test("intersect is commutative", fn()
        check(gen-pair(gen-list(gen-int(0,50)), gen-list(gen-int(0,50))), intersect-is-commutative)
      ),
      test("difference removes exactly the second set", fn()
        check(gen-pair(gen-list(gen-int(0,50)), gen-list(gen-int(0,50))), difference-removes)
      ),
      test("a union contains both operands", fn()
        check(gen-pair(gen-list(gen-int(0,50)), gen-list(gen-int(0,50))), union-is-a-superset)
      ),
      test("a set holds no duplicates", fn()
        check(gen-list(gen-int(0,20)), no-duplicates)
      ),
    ]),
  ])
