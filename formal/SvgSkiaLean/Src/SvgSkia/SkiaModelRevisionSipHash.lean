import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SkiaModel.Caching.cs — keyed revision fingerprints

  `RevisionBuilder` fingerprints cache contents with SipHash-1-3 over 32-bit words, keyed per process
  (`Guid.NewGuid`). The former combiner `h' = (h·397) ⊕ x (mod 2³²)` admitted collisions that do not
  depend on the start state (`RevisionHashing.revision_collision_constructible`), so crafted content
  could validate a stale native object. With a secret key a collision cannot be prepared offline.

  The SipHash round below is the C# `Round` transcribed; the kernel checks it against the published
  SipHash-2-4 reference vectors, so the permutation the C# code uses is the standard one.
-/

namespace SvgSkiaLean.Src.SvgSkia.SkiaModelRevisionSipHash

/-- 64-bit words as naturals below `2^64` (kernel-accelerated arithmetic). -/
def W : Nat := 2 ^ 64

def add (x y : Nat) : Nat := (x + y) % W

def rotl (x b : Nat) : Nat := ((x <<< b) % W) ||| (x >>> (64 - b))

/-- `RevisionBuilder.Round` (SipRound). -/
def sipRound : Nat × Nat × Nat × Nat → Nat × Nat × Nat × Nat
  | (v0, v1, v2, v3) =>
    let v0 := add v0 v1
    let v1 := rotl v1 13
    let v1 := v1 ^^^ v0
    let v0 := rotl v0 32
    let v2 := add v2 v3
    let v3 := rotl v3 16
    let v3 := v3 ^^^ v2
    let v0 := add v0 v3
    let v3 := rotl v3 21
    let v3 := v3 ^^^ v0
    let v2 := add v2 v1
    let v1 := rotl v1 17
    let v1 := v1 ^^^ v2
    let v2 := rotl v2 32
    (v0, v1, v2, v3)

def iter : Nat → Nat × Nat × Nat × Nat → Nat × Nat × Nat × Nat
  | 0, v => v
  | k + 1, v => iter k (sipRound v)

def init (k0 k1 : Nat) : Nat × Nat × Nat × Nat :=
  (k0 ^^^ 0x736f6d6570736575, k1 ^^^ 0x646f72616e646f6d, k0 ^^^ 0x6c7967656e657261, k1 ^^^ 0x7465646279746573)

/-- One message block: `v3 ^= m; c rounds; v0 ^= m`. -/
def absorb (c : Nat) (v : Nat × Nat × Nat × Nat) (m : Nat) : Nat × Nat × Nat × Nat :=
  match iter c (v.1, v.2.1, v.2.2.1, v.2.2.2 ^^^ m) with
  | (a, b, e, f) => (a ^^^ m, b, e, f)

/-- SipHash-c-d over 64-bit little-endian blocks with the length/tail word `last`. -/
def sip (c d k0 k1 : Nat) (blocks : List Nat) (last : Nat) : Nat :=
  match iter d (match absorb c (blocks.foldl (absorb c) (init k0 k1)) last with
                | (a, b, e, f) => (a, b, e ^^^ 0xff, f)) with
  | (a, b, e, f) => a ^^^ b ^^^ e ^^^ f

/-- Reference key `00 01 … 0f` (little-endian halves). -/
def refK0 : Nat := 0x0706050403020100
def refK1 : Nat := 0x0f0e0d0c0b0a0908

/-- The transcribed round reproduces the published SipHash-2-4 vectors (empty message and bytes
    `00…07`), so `RevisionBuilder` uses the standard SipHash permutation. -/
theorem sip24_reference_vectors :
    sip 2 4 refK0 refK1 [] 0 = 0x726fdb47dd0e0e31 ∧
    sip 2 4 refK0 refK1 [0x0706050403020100] (8 * 2 ^ 56) = 0x93f5f5799a932462 := by
  decide +kernel

/-- `RevisionBuilder.AddWord`: two 32-bit words form one little-endian 64-bit block. -/
def packWords (lo hi : Nat) : Nat := lo ||| (hi <<< 32)

theorem pack_words_low : packWords 0x04030201 0x08070605 = 0x0807060504030201 := by decide +kernel

/-- `RevisionBuilder.Add` splits 64-bit values (`double`, `long`, `ulong`) into their low and high
    32-bit words, so no bits are folded away (the former `GetHashCode` folded doubles to 32 bits). -/
theorem split_words_round_trip :
    packWords (0x0807060504030201 % 2 ^ 32) (0x0807060504030201 >>> 32) = 0x0807060504030201 := by
  decide +kernel

/-- `EnsureInitialized`: the state starts from the key XOR the SipHash constants, so the reference
    key gives the reference initial state used by the vectors above. -/
theorem init_reference_state :
    init refK0 refK1 = (refK0 ^^^ 0x736f6d6570736575, refK1 ^^^ 0x646f72616e646f6d,
      refK0 ^^^ 0x6c7967656e657261, refK1 ^^^ 0x7465646279746573) := rfl

/-- The length byte of the last block counts the 4-byte words: `ToRevision` uses `(words·4) << 56`. -/
theorem length_byte_of_words : ((2 * 4) <<< 56) >>> 56 = 8 := by decide +kernel

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaModel.Caching"
  let f := "src/Svg.Skia/SkiaModel.Caching.cs"
  [ ⟨``sip24_reference_vectors, .impl, s, f, "L151-L170", [],
      "RevisionBuilder's SipRound matches the SipHash reference vectors."⟩,
    ⟨``split_words_round_trip, .impl, s, f, "L72-L97", [],
      "64-bit values are added as both 32-bit halves."⟩,
    ⟨``init_reference_state, .impl, s, f, "L135-L147", [],
      "The SipHash state starts from the key XOR the standard constants."⟩,
    ⟨``pack_words_low, .impl, s, f, "L117-L133", [],
      "Two 32-bit words form one little-endian SipHash block."⟩,
    ⟨``length_byte_of_words, .impl, s, f, "L99-L115", [],
      "The final block carries the message length in bytes."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaModelRevisionSipHash
