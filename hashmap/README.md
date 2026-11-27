# hashmap

A persistent hash map and hash set: a weight-balanced binary search tree
ordered by the *hash* of the key, with a bucket at each node holding every
entry whose key hashes to that value. Ordering by the hash rather than by the
key means a key type only has to supply `hash` and `(==)`, not a total order,
and using a tree rather than an array of buckets avoids bitwise arithmetic on
Koka's arbitrary-precision `:int`. It is persistent, so an update shares
everything it did not touch and a previous version stays valid.

## Public API

### `hashmap/map` — the map

| declaration | signature | what it is |
| --- | --- | --- |
| `hmap<k,v>` | `type { Tip; Bin(size, nodes, hash, bucket, left, right) }` | The map. `size` counts entries, so `size` is O(1); `nodes` counts `Bin`s and is the weight the balancer uses. See [the two counts](#the-two-counts) |
| `empty` | `() : hmap<k,v>` | |
| `is-empty` | `(m : hmap<k,v>) : bool` | |
| `size` | `(m : hmap<k,v>) : int` | |
| `lookup` | `(m, key : k, ?hash, ?(==)) : div maybe<v>` | |
| `contains` | `(m, key : k, ?hash, ?(==)) : div bool` | |
| `get` | `(m, key : k, default : v, ?hash, ?(==)) : div v` | |
| `insert` | `(m, key : k, value : v, ?hash, ?(==)) : div hmap<k,v>` | Replaces any existing entry |
| `insert-with` | `(m, key, value, combine : (v, v) -> v, ?hash, ?(==)) : div hmap<k,v>` | `combine(old, new)` when the key is present |
| `update` | `(m, key, f : (v) -> v, ?hash, ?(==)) : div hmap<k,v>` | Applies `f` only if the key is there |
| `alter` | `(m, key, f : maybe<v> -> maybe<v>, ?hash, ?(==)) : div hmap<k,v>` | Insert, replace, or remove in one API |
| `remove` | `(m, key, ?hash, ?(==)) : div hmap<k,v>` | |
| `pop` | `(m, key, ?hash, ?(==)) : div maybe<(v,hmap<k,v>)>` | Removed value and remaining map |
| `list` | `(m) : div list<(k,v)>` | All entries in iteration order |
| `keys` / `values` | `(m) : div list<k>` / `div list<v>` | |
| `hmap` | `(xs : list<(k,v)>, ?hash, ?(==)) : div hmap<k,v>` | From an association list; later entries win |
| `foreach` | `(m, action : (k, v) -> <div\|e> ()) : <div\|e> ()` | |
| `fold` | `(m, init, f : (a,k,v) -> <div\|e> a) : <div\|e> a` | Iteration-order fold without an intermediate list |
| `map` | `(m, f : (v) -> v2) : div hmap<k,v2>` | Values only; the tree shape is preserved |
| `map-with-key` | `(m, f : (k,v) -> v2) : div hmap<k,v2>` | Value transform with its key |
| `filter` | `(m, pred : (k, v) -> bool, ?hash, ?(==)) : div hmap<k,v>` | Rebuilds |
| `filter-map` | `(m, f : (k,v) -> maybe<v2>, ?hash, ?(==)) : div hmap<k,v2>` | Transform and filter together |
| `union` / `union-with` | `(a, b, combine?, ?hash, ?(==)) : div hmap<k,v>` | `union` is left-biased |
| `intersect` / `intersection-with` | `(a, b, combine?, ?hash, ?(==)) : div hmap` | Keep common keys; optionally combine values of different types |
| `difference` | `(a, b, ?hash, ?(==)) : div hmap<k,v>` | Remove keys present in `b` |
| `(==)` | `(m1, m2, ?hash, ?key/(==), ?val/(==)) : div bool` | Same entries, regardless of tree shape or bucket order |
| `show` | `(m, ?kshow, ?vshow) : div string` | |
| `is-balanced` / `is-ordered` | `(m) : div bool` | The tree invariants, exposed so tests can check them after every operation rather than only checking observable behaviour |

### `hashmap/set` — the set

A distinct type over `hmap<k,()>` rather than an alias, because an alias would
make every set operation overload-ambiguous with the map operation of the same
name.

| declaration | signature | what it is |
| --- | --- | --- |
| `hset<k>` | `value struct { entries : hmap<k,()> }` | |
| `empty` | `() : hset<k>` | |
| `is-empty` / `is-notempty` / `size` | `(s : hset<k>) : bool` / `int` | |
| `singleton` | `(key : k, ?hash, ?(==)) : div hset<k>` | |
| `insert` / `remove` | `(s, key : k, ?hash, ?(==)) : div hset<k>` | |
| `member` / `contains` | `(s, key : k, ?hash, ?(==)) : div bool` | |
| `list` | `(s) : div list<k>` | |
| `hset` | `(xs : list<k>, ?hash, ?(==)) : div hset<k>` | |
| `union` / `intersect` / `difference` / `symmetric-difference` | `(a, b, ?hash, ?(==)) : div hset<k>` | |
| `subset` / `proper-subset` / `superset` / `disjoint` | `(a, b, ?hash, ?(==)) : div bool` | |
| `foreach` / `fold` | `(s, action, ...)` | Iteration-order traversal |
| `filter` / `map` | `(s, f, ?hash, ?(==)) : div hset` | `map` rebuilds and deduplicates transformed keys |
| `(==)` | `(a, b, ?hash, ?(==)) : div bool` | |
| `show` | `(s, ?show) : div string` | |

### The two counts

A node stores both the number of entries beneath it and the number of nodes.
They coincide only while every bucket holds exactly one entry, which is to say
only while no two keys collide — and the whole point of the bucket is that they
sometimes do.

Only the node count may be used for balancing. A rotation moves nodes; an
entry can only leave a bucket by being removed. So a balance invariant stated
on the entry count is one no rotation can restore: insert one key hashing to 1
and two keys hashing to 0, and the tree is a root with a two-entry child and no
right sibling. `rotate-right` cannot change that entry-count relation.
`map-test.kk` checks the node-count invariant under a colliding hash.

### What a key type must supply

`?hash : k -> int` and `?(==) : (k,k) -> bool`, with the usual requirement:

> if `a == b` then `hash(a) == hash(b)`

Use the same hash and equality for the lifetime of a map and for both operands
of a combining operation. Bulk algebra compares the hashes already stored in
the operands. A hash may be negative or larger than a machine word. Poor
distribution makes lookups scan longer buckets but does not change which keys
match.

## Complexity

Let `n` be the number of entries and `d` the number of distinct hashes. For
lookups, `b` is the length of the matching bucket; for updates it counts the
entries in all rebuilt buckets, which are traversed to maintain entry counts.

| operation | cost |
| --- | --- |
| `lookup`, `contains`, `get` | O(log(d + 1) + b) |
| `insert`, `insert-with`, `remove` | O(log(d + 1) + b), rebuilding O(log(d + 1)) nodes |
| `update` | A lookup and, if the key exists, an insert |
| `size`, `is-empty` | O(1) |
| `list`, `keys`, `values`, `foreach`, `fold`, `map`, `map-with-key` | O(n) |
| `filter`, `filter-map`, `hmap` | O(n log n) with no collisions — every surviving entry is reinserted |
| map/set `union`, `union-with`, `intersect`, `intersection-with`, `difference` | See below |
| `(==)` | O(n log n) with no collisions |
| `subset` (sets) | One membership test per element of the prospective subset, stopping at the first miss |

Bulk algebra splits the larger subtree at a hash from the smaller subtree,
recurses on the two ranges, then joins the results. It can share subtrees
without visiting their keys. For `p <= q` distinct hashes, the split/join tree
work is O(p log(q/p + 1)) when bucket processing takes constant time. With
collisions, rebuilding a node also counts the entries in its bucket, and
resolving a match between two buckets uses key equality, not just hash
comparison. A small batch in a heavily skewed operation may instead use point
operations to avoid building temporary split trees.

Run `./run-benchmarks.sh hashmap` from the repository root for point operations
at three sizes and map/set algebra on prebuilt operands. Algebra rows count
whole calls at the sizes shown; the workloads include overlap, disjoint hash
ranges, interleaved disjoint keys, skew in both directions, and forced
collisions. Algebra checksums also cover the result's traversal order.

### Across languages

![Map insertion and lookup in Koka, C++, Go, and Python](../benchmarks/cross/figures/data-hashmap-insert-lookup.svg)

Each implementation inserts the same integer keys and values, looks them all
up, and prints the same checksum. See the
[ten-run time/RSS methodology](../benchmarks/cross/README.md).

## Worked example

```koka
import hashmap/map
import hashmap/set

// The map resolves `?hash` implicitly by name, which is why this is called
// `int/hash` rather than something descriptive.
pub fun int/hash( i : int ) : int
  (i * 2654435761) % 1000003

fun main()
  val counts = hmap([("apples", 3), ("pears", 1)], ?hash = fn(s : string) s.count)
  match counts.lookup("apples", ?hash = fn(s : string) s.count)
    Just(n) -> println("apples: " ++ n.show)
    Nothing -> println("no apples")

  // With a `hash` in scope for the key type, no explicit argument is needed.
  val m = hmap([(1, "one"), (2, "two"), (3, "three")])
  println(m.size.show ++ " entries")
  match m.lookup(2)
    Just(name) -> println("2 is " ++ name)
    Nothing    -> println("2 is missing")

  // Persistence: `m` is unchanged by the insert.
  val m2 = m.insert(4, "four")
  println(m.size.show ++ " then " ++ m2.size.show)     // 3 then 4

  val evens = hset([2, 4, 6])
  val small = hset([1, 2, 3, 4])
  println(evens.intersect(small).size.show)            // 2
```

## Limits

- Iteration order is ascending hash value, and within one bucket
  least-recently-inserted first. That is deterministic for a given sequence of
  operations and a given `hash`, but it is not insertion order and not
  key order, and it changes if the `hash` function changes. Do not rely on it
  for output a user sees — sort explicitly.
- **A bad hash can put every entry in one bucket.** This makes a lookup
  linear and can make algebra quadratic in the number of entries.
- `filter`, `filter-map`, and `hmap` reinsert entries rather than working on
  the tree directly.
- **Map algebra compares keys within equal-hash buckets.** `union` is
  left-biased; `union-with` calls `combine(left, right)`. Both keep left keys
  in their existing bucket order, then append right-only keys in their order.
  `intersect` keeps the left key and value; `intersection-with` keeps the left
  key and calls `combine(left, right)`. Intersection and difference preserve
  the order of the surviving left keys.
- **`map` changes only the values.** Changing keys would change hashes and
  therefore the tree, so it would have to rebuild; that is `hmap(m.list.map(..))`
  and is left explicit.
