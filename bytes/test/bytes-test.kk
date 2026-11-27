import kktest/assert
import kktest/runner
import kktest/prop
import bytes/bytes

// Explicit renderers: `.show` on a `maybe` is ambiguous once several `show`
// instances are in scope, and a test should say which one it means.
fun mi( m : maybe<int> ) : string
  match m
    Just(x) -> "Just(" ++ x.show ++ ")"
    Nothing -> "Nothing"

fun ms( m : maybe<string> ) : string
  match m
    Just(x) -> "Just(" ++ x.show ++ ")"
    Nothing -> "Nothing"

fun ord( o : order ) : string
  match o
    Lt -> "Lt"
    Eq -> "Eq"
    Gt -> "Gt"

fun bs( xs : list<int> ) : bytes/bytes/bytes
  from-list(xs)

fun octets( b : bytes/bytes/bytes ) : string
  b.list.show

fun split-rejoins( p : (string, int) ) : bool
  val b = from-string(p.fst)
  (b.take(p.snd) ++ b.drop(p.snd)) == b

fun builder-matches-concat( ss : list<string> ) : bool
  val built = ss.foldl(builder-empty(), fn(acc, s) acc.snoc-string(s)).finish
  built == concat(ss.map(from-string))

fun main()
  run-tests([
    group("construction", [
      test("empty", fn()
        assert-equal(bytes-empty.length, 0)
        assert-true(bytes-empty.is-empty)
      ),
      test("from a string is its utf-8 encoding", fn()
        assert-equal(from-string("abc").length, 3)
        assert-equal(from-string("é").length, 2)      // U+00E9 is two octets
      ),
      test("from a list of octets", fn()
        assert-equal(bs([1,2,3]).length, 3)
        assert-equal(bs([1,2,3]).octets, [1,2,3].show)
      ),
      test("octet values wrap at 256", fn()
        assert-equal(bs([256, 257]).octets, [0,1].show)
      ),
      test("replicate", fn()
        assert-equal(bytes/replicate(7, 4).octets, [7,7,7,7].show)
        assert-equal(bytes/replicate(7, 0).length, 0)
      ),
    ]),

    group("indexing", [
      test("in range", fn()
        assert-equal(mi(bs([10,20,30]).at(1)), "Just(20)")
      ),
      test("out of range is Nothing, not a crash", fn()
        assert-equal(mi(bs([10]).at(-1)), "Nothing")
        assert-equal(mi(bs([10]).at(1)), "Nothing")
        assert-equal(mi(bytes-empty.at(0)), "Nothing")
      ),
      // `at` hands the index to C, where it is clamped to a machine word: an
      // index far beyond one must not wrap around into range.
      test("an index too big for a machine word is Nothing, not a wrap", fn()
        assert-equal(mi(bs([10,20,30]).at(1180591620717411303424)), "Nothing")
        assert-equal(mi(bs([10,20,30]).at(-1180591620717411303424)), "Nothing")
      ),
      test("at-exn throws out of range", fn()
        assert-throws({ bs([10]).at-exn(5) }, containing = "out of range")
      ),
    ]),

    group("slicing", [
      test("basic", fn()
        val b = bs([0,1,2,3,4])
        assert-equal(b.slice(1, 3).octets, [1,2,3].show)
        assert-equal(b.take(2).octets, [0,1].show)
        assert-equal(b.drop(3).octets, [3,4].show)
      ),
      test("clamps instead of failing", fn()
        val b = bs([0,1,2])
        assert-equal(b.slice(-5, 100).octets, [0,1,2].show)
        assert-equal(b.slice(10, 5).length, 0)
        assert-equal(b.take(100).length, 3)
        assert-equal(b.drop(100).length, 0)
      ),
    ]),

    group("concatenation", [
      test("cat", fn()
        assert-equal((bs([1,2]) ++ bs([3])).octets, [1,2,3].show)
        assert-equal((bytes-empty ++ bs([1])).octets, [1].show)
        assert-equal((bs([1]) ++ bytes-empty).octets, [1].show)
      ),
      test("concat of a list", fn()
        assert-equal(concat([bs([1]), bs([2,3]), bytes-empty]).octets, [1,2,3].show)
        assert-equal(bytes/concat([]).length, 0)
      ),
    ]),

    group("searching", [
      test("index-of", fn()
        val b = from-string("hello world")
        assert-equal(mi(b.index-of(from-string("world"))), "Just(6)")
        assert-equal(mi(b.index-of(from-string("zzz"))), "Nothing")
        assert-equal(mi(b.index-of(from-string("o"), 5)), "Just(7)")
      ),
      // The scan skips ahead with `memchr` and rejects a candidate on its last
      // octet, so the cases that exercise those: a needle whose first octet
      // repeats, a match at the very end, a one-octet needle, an empty needle,
      // and a starting point past the end.
      test("index-of over repeated and boundary needles", fn()
        val b = from-string("aaaaab")
        assert-equal(mi(b.index-of(from-string("aaab"))), "Just(2)")
        assert-equal(mi(b.index-of(from-string("aaac"))), "Nothing")
        assert-equal(mi(b.index-of(from-string("ab"))), "Just(4)")
        assert-equal(mi(b.index-of(from-string("b"))), "Just(5)")
        assert-equal(mi(b.index-of(from-string("aaaaab"))), "Just(0)")
        assert-equal(mi(b.index-of(from-string("aaaaabb"))), "Nothing")
        assert-equal(mi(b.index-of(from-string("a"), 4)), "Just(4)")
        assert-equal(mi(b.index-of(from-string("a"), 5)), "Nothing")
        assert-equal(mi(b.index-of(bytes-empty, 3)), "Just(3)")
        assert-equal(mi(b.index-of(bytes-empty, 99)), "Nothing")
        assert-equal(mi(b.index-of(from-string("a"), 99)), "Nothing")
        assert-equal(mi(bytes-empty.index-of(from-string("a"))), "Nothing")
      ),
      test("starts-with", fn()
        assert-true(from-string("hello").starts-with(from-string("hel")))
        assert-false(from-string("hello").starts-with(from-string("world")))
        assert-true(from-string("hello").starts-with(bytes-empty))
        assert-false(from-string("he").starts-with(from-string("hello")))
      ),
      test("suffix, contains, and stripping", fn()
        val b = from-string("hello.txt")
        assert-true(b.ends-with(from-string(".txt")))
        assert-true(b.ends-with(bytes-empty))
        assert-false(b.ends-with(from-string(".json")))
        assert-true(b.contains(from-string("lo.t")))
        assert-false(b.contains(from-string("world")))
        match b.strip-prefix(from-string("hello"))
          Just(rest) -> assert-equal(rest.to-string-lossy, ".txt")
          Nothing -> assert-true(False, "expected prefix")
        match b.strip-suffix(from-string(".txt"))
          Just(rest) -> assert-equal(rest.to-string-lossy, "hello")
          Nothing -> assert-true(False, "expected suffix")
        assert-true(b.strip-prefix(from-string("no")).is-nothing)
        assert-true(b.strip-suffix(from-string("no")).is-nothing)
      ),
      test("split", fn()
        val parts = from-string("a,b,,c").split(44)   // ','
        assert-equal(parts.length, 4)
        assert-equal(parts.map(to-string-lossy).show, ["a","b","","c"].show)
      ),
      test("split with no separator yields one part", fn()
        assert-equal(from-string("abc").split(44).length, 1)
        assert-equal(bytes-empty.split(44).length, 1)
      ),
      test("split-on handles multi-octet separators", fn()
        val parts = from-string("a--b----c").split-on(from-string("--"))
        assert-equal(parts.map(to-string-lossy).show, ["a","b","","c"].show)
        assert-equal(from-string("abc").split-on(from-string("")).map(to-string-lossy).show,
                     ["abc"].show)
        assert-equal(from-string("abc").split-on(from-string("xyz")).map(to-string-lossy).show,
                     ["abc"].show)
      ),
    ]),

    group("text conversion", [
      test("round trips valid utf-8", fn()
        assert-equal(ms(from-string("hello é世").to-string), ms(Just("hello é世")))
      ),
      test("rejects invalid utf-8", fn()
        assert-equal(ms(bs([0x80]).to-string), "Nothing")               // lone continuation
        assert-equal(ms(bs([0xC3]).to-string), "Nothing")               // truncated
        assert-equal(ms(bs([0xC0, 0xAF]).to-string), "Nothing")         // overlong '/'
        assert-equal(ms(bs([0xED, 0xA0, 0x80]).to-string), "Nothing")   // surrogate
        assert-equal(ms(bs([0xF5, 0x80, 0x80, 0x80]).to-string), "Nothing") // above U+10FFFF
      ),
      test("embedded NUL is an ordinary octet", fn()
        val b = bs([97, 0, 98])
        assert-equal(b.length, 3)
        assert-true(b.to-string.is-just)
      ),
      test("lossy decoding replaces invalid sequences", fn()
        val s = bs([97, 0x80, 98]).to-string-lossy
        assert-true(s.contains("a"))
        assert-true(s.contains("b"))
      ),
      test("hex", fn()
        assert-equal(bs([0, 15, 255]).to-hex, "000fff")
        assert-equal(bytes-empty.to-hex, "")
      ),
      test("hex decoding", fn()
        match from-hex("000fFf")
          Just(b) -> assert-equal(b.octets, [0,15,255].show)
          Nothing -> assert-true(False, "valid hex was rejected")
        assert-true(from-hex("").is-just)
        assert-true(from-hex("0").is-nothing)
        assert-true(from-hex("gg").is-nothing)
        assert-true(from-hex("0x10").is-nothing)
        assert-true(from-hex("aa bb").is-nothing)
      ),
    ]),

    group("equality, ordering, hashing", [
      test("equality is by content", fn()
        assert-true(bs([1,2]) == bs([1,2]))
        assert-true(bs([1,2]) != bs([1,3]))
        assert-true(bs([1,2]) != bs([1,2,3]))
        assert-true(bytes-empty == bytes-empty)
      ),
      test("ordering is lexicographic, shorter first on a prefix", fn()
        assert-equal(ord(bytes/compare(bs([1,2]), bs([1,3]))), "Lt")
        assert-equal(ord(bytes/compare(bs([1,2]), bs([1,2]))), "Eq")
        assert-equal(ord(bytes/compare(bs([1,2]), bs([1]))), "Gt")
      ),
      test("equal values hash equally", fn()
        // built two different ways, so the assertion can actually fail
        assert-equal(from-string("hello").hash, bs([104,101,108,108,111]).hash)
        assert-equal((bs([1]) ++ bs([2])).hash, bs([1,2]).hash)
        assert-true(bytes-empty.hash >= 0)
        // the high-octet case the ASCII generator can never reach
        assert-true(bs([255,255,255,255,255,255,255,255]).hash >= 0)
      ),
      test("hash is never negative", fn()
        check(gen-string(), fn(s) from-string(s).hash >= 0)
      ),
    ]),

    group("integer encoding", [
      test("big endian round trip", fn()
        assert-equal(mi(be16(0x1234).read-be16), "Just(4660)")
        assert-equal(mi(be32(0x12345678).read-be32), "Just(305419896)")
        assert-equal(mi(be16(0).read-be16), "Just(0)")
        assert-equal(mi(be16(65535).read-be16), "Just(65535)")
      ),
      test("little endian round trip", fn()
        assert-equal(mi(le16(0x1234).read-le16), "Just(4660)")
        assert-equal(mi(le32(0x12345678).read-le32), "Just(305419896)")
      ),
      test("64-bit integer round trip", fn()
        val n = 0x0123456789abcdef
        assert-equal(mi(be64(n).read-be64), mi(Just(n)))
        assert-equal(mi(le64(n).read-le64), mi(Just(n)))
        assert-equal(be64(n).to-hex, "0123456789abcdef")
        assert-equal(le64(n).to-hex, "efcdab8967452301")
        assert-equal(mi(bs([1,2,3,4,5,6,7]).read-be64), "Nothing")
      ),
      test("endianness really differs", fn()
        assert-equal(be16(0x0102).octets, [1,2].show)
        assert-equal(le16(0x0102).octets, [2,1].show)
      ),
      test("bounded reads do not run off the end", fn()
        assert-equal(mi(bs([1]).read-be16), "Nothing")
        assert-equal(mi(bs([1,2,3]).read-be32), "Nothing")
        assert-equal(mi(bytes-empty.read-be16), "Nothing")
      ),
    ]),

    group("builder", [
      test("appends", fn()
        val b = builder-empty().snoc-byte(1).snoc(bs([2,3])).snoc-string("A")
        assert-equal(b.length, 4)
        assert-equal(b.finish.octets, [1,2,3,65].show)
      ),
      test("finish leaves the builder reusable and empty", fn()
        val b = builder-empty().snoc-byte(1)
        assert-equal(b.finish.octets, [1].show)
        assert-equal(b.length, 0)
        assert-equal(b.snoc-byte(2).finish.octets, [2].show)
      ),
      test("reserve does not change the contents", fn()
        val b = builder-empty(1).snoc-byte(7).reserve(1000).snoc-byte(8)
        assert-equal(b.finish.octets, [7,8].show)
      ),
      test("many appends stay correct across growth", fn()
        var b := builder-empty(1)
        var i := 0
        while { i < 5000 }
          b := b.snoc-byte(i % 256)
          i := i + 1
        val out = b.finish
        assert-equal(out.length, 5000)
        assert-equal(mi(out.at(0)), "Just(0)")
        assert-equal(mi(out.at(4999)), mi(Just(4999 % 256)))
      ),
    ]),

    group("properties", [
      test("round trips through a string", fn()
        check(gen-string(), fn(s) from-string(s).to-string == Just(s))
      ),
      test("length of a concatenation is the sum", fn()
        check(gen-pair(gen-string(), gen-string()),
              fn(p) (from-string(p.fst) ++ from-string(p.snd)).length ==
                    from-string(p.fst).length + from-string(p.snd).length)
      ),
      test("take n ++ drop n is the original", fn()
        check(gen-pair(gen-string(), gen-nat(50)), split-rejoins)
      ),
      test("equality agrees with string equality", fn()
        check(gen-pair(gen-string(), gen-string()),
              fn(p) (from-string(p.fst) == from-string(p.snd)) == (p.fst == p.snd))
      ),
      test("a builder equals the concatenation it was fed", fn()
        check(gen-list(gen-string()), builder-matches-concat)
      ),
      test("hex encoding and decoding round trip", fn()
        check(gen-string(), fn(s) from-hex(from-string(s).to-hex) == Just(from-string(s)))
      ),
    ]),
  ])
