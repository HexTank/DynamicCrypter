# DynamicCrypter

A lightweight, single-header C++17 library for compile-time polymorphic string encryption.

Inspired by skCrypter. Every string gets its own algorithm assembled from four independent dimensions: keystream generator, per-character combiner, chaining mode, and processing order. Each call site selects those dimensions from a hash of the source position, the compiler counter, and an optional per-build salt. The result is 1200 algorithm shapes from a few hundred lines of code, and the test suite verifies every one of them at compile time.

## Key features

- **Four orthogonal dimensions.** 8 keystream generators, 10 combiners, 3 modes, and 5 processing orders produce 1200 shapes, all reachable.
- **Polymorphic per call site.** No two call sites share a key, an algorithm, or a binary layout.
- **Optional per-build salt.** With `-DDYNAMICCRYPTER_BUILD_SALT=ON`, no two builds of the same source share keys, ciphertext bytes, or signatures.
- **One object, one string.** `CRYPT_STR()` returns a small object that owns its buffer and flips between plain and cipher through `get()`, `decrypt()`, `encrypt()`, `isEncrypted()`, and `clear()`. C++ manages the lifetime.
- **Read-only ciphertext.** The encrypted bytes are a `static const` compile-time constant that nothing writes to. A site is never decoded in place and never carries a writable copy of the plaintext.
- **Every path ends in a wipe.** `clear()` wipes the buffer, and the destructor calls it when the object goes out of scope.
- **Header-only.** Drop `DynamicCrypter.hpp` into your project.
- **Portable.** The library uses no compiler-specific extension, no `<immintrin.h>`, and no architecture-specific requirement. It builds with MSVC, GCC, Clang, ICC, and any other conforming C++17 compiler on x86, x64, ARM, RISC-V, and other targets.
- **Self-verifying.** The transforms are constant expressions, so the test suite proves a full encrypt and decrypt round trip for every dimension, seed, and character type at compile time.
- **Hard to constant-fold.** The run-time decode reads ciphertext through a `volatile` view, so a release optimizer cannot evaluate the decode at compile time and emit the plaintext as data. See [What this does and does not buy you](#what-this-does-and-does-not-buy-you).

## Compiler support

| Requirement | Detail |
| --- | --- |
| Language | C++17 (`/std:c++17`, `-std=c++17`) |
| Toolchains | MSVC 2017+, GCC 7+, Clang 5+, ICC, and other conforming C++17 compilers |
| Architectures | Any |
| Character types | `char`, `wchar_t`, `char16_t`, and `char32_t` at 1, 2, and 4 byte widths. Wider types are refused at compile time. |

The header checks its own configuration, so including it without C++17 produces:

```
error: DynamicCrypter requires C++17 or newer: use /std:c++17 (MSVC) or -std=c++17 (GCC/Clang).
```

On MSVC, `/Zc:__cplusplus` is recommended. The header reads `_MSVC_LANG`, so it works without that flag, but other code in your project may depend on a correct `__cplusplus`.

## Continuous integration

[![CI](https://github.com/HexTank/DynamicCrypter/actions/workflows/ci.yml/badge.svg)](https://github.com/HexTank/DynamicCrypter/actions/workflows/ci.yml)

`.github/workflows/ci.yml` builds and tests the library on every push to `main` and every pull request:

| Job | Covers |
| --- | --- |
| `linux` | GCC 12, 13, and 14, and Clang 16, 17, and 18 on x86-64, Debug and Release |
| `linux-older` | GCC 10 and 11 and Clang 12 and 14, the older end of the range |
| `linux-arm64` | GCC and Clang on arm64 Linux |
| `linux-i386` | 32-bit x86 (`-m32`) with GCC and Clang |
| `standards` | C++17, C++20, and C++23 |
| `sanitizers` | AddressSanitizer and UndefinedBehaviorSanitizer |
| `warnings`, `warnings-msvc` | `-Wall -Wextra -Wpedantic -Wshadow -Werror`, and `/W4 /WX` |
| `rejects-cxx14` | compiling without C++17 must fail with the intended message, not a wall of template errors |
| `salt` | the salt is off and reproducible by default, applied on request, and changes both the site hash and the binary |
| `macos` | AppleClang on arm64 macOS 15 |
| `msvc` | MSVC x64 and Win32, Debug and Release, plus one C++20 build |
| `mingw` | MinGW-w64 GCC on Windows, where the platform is Windows but `_MSC_VER` is not defined |

`ci-status` aggregates these jobs into one check, so branch protection only needs to require that single job.

The oldest compilers in the table are not installed on any GitHub runner image. They are supported by construction, because the header uses no extension those compilers lack, but CI does not exercise them. The version lists track the compilers on the runner images. If a version disappears, the affected leg fails with an `Unable to locate package` error, and only the matrix list needs editing.

## Quick start

### 1. Include and protect

```cpp
#include <iostream>
#include "DynamicCrypter.hpp"

int main() {
    // Each of these strings compiles into a completely distinct algorithm
    std::cout << CRYPT_STR("Hello World! This uses one flavour.") << std::endl;
    std::cout << CRYPT_STR("Critical System Component Initiated.") << std::endl;
    std::cout << CRYPT_STR("https://secure-endpoint.local") << std::endl;

    return 0;
}
```

`CRYPT_STR(...)` returns a small object that owns the string and converts implicitly to `const CharType*`, so it streams, prints, and compares like the pointer it wraps:

```cpp
std::cout << CRYPT_STR("streamed directly");      // lives for the whole statement
std::wcout << CRYPT_STR(L"wide as well").get();   // .get() for a wide stream, see below
printf("%s\n", CRYPT_STR("needs .get()").get());

auto message = CRYPT_STR("valid while message exists");
std::string copy(message);        // implicit conversion
std::cout << message.get();       // .get(), .c_str(), .data(), .size()
// the object's buffer is cleared here, when `message` goes out of scope
```

Variadic argument lists never apply user-defined conversions, so `printf("%s", CRYPT_STR(...))` passes the wrapper object instead of the pointer. Use `.get()`. The same applies to wide streams. `std::wcout << CRYPT_STR(L"...")` prints the pointer because the wide-string inserter is a function template, and template argument deduction cannot see through the user-defined conversion. The `const void*` overload wins. `std::wcout << CRYPT_STR(L"...").get()` prints the text. The `char` case does not need `.get()` because narrow streams have a plain `const char*` member overload.

Several objects can be alive at once, and each owns its own buffer. Two `CRYPT_STR(...)` calls at different call sites are independent, for example `CRYPT_STR("x") == CRYPT_STR("y")`. Re-entering the same call site is independent as well because there is no shared per-site state to keep in step.

The characters have to come from a string literal or an array with static storage duration. Each call site seeds itself from one `static const` blob, built inside a lambda that captures nothing. A function-local array is therefore refused at compile time instead of silently reusing the first ciphertext it produced.

### 2. Pointer lifetime

The pointer returned by `CRYPT_STR()` is valid for as long as the object returned by the macro is alive, because that object owns the buffer the pointer points into:

```cpp
// OK: the temporary lives until the end of the full expression
std::cout << CRYPT_STR("hello") << std::endl;

// OK: the object is alive
auto text = CRYPT_STR("hello");
std::cout << text << std::endl;

// WRONG: the object dies at the end of this statement and takes its buffer with
// it; `dangling` points at storage whose lifetime has ended
const char* dangling = CRYPT_STR("hello");
```

If the characters have to live in a variable, go into a container, be returned from a function, or be handed to a C API, copy them into storage you own:

```cpp
std::string owned(CRYPT_STR("outlives the statement"));

std::vector<std::string> items = {
    CRYPT_STR("Array Element A").get(),
    CRYPT_STR("Array Element B").get(),
};
```

### 3. The object's state machine

The object holds one buffer and tracks which of its three states it is in. Every read decodes first when needed, so there is no separate question about whether the buffer is plaintext at the point of use:

```cpp
auto credential = CRYPT_STR("correct horse battery staple");

use(credential);           // decodes on use
credential.encrypt();      // ciphertext is back in the object's own buffer
credential.isEncrypted();  // true

use(credential);           // decodes again, with no extra call
credential.clear();        // zeroed: the string is gone for good
```

| Method | Effect |
| --- | --- |
| `get()`, `c_str()`, `data()`, `operator const CharType*()` | decode if needed, hand out the text |
| `decrypt()` | the explicit form of the same operation; a no-op when already plain |
| `encrypt()` | recompute the ciphertext into the object's own buffer |
| `isEncrypted()` | report whether the buffer holds ciphertext |
| `clear()` | zero the buffer; a cleared object stays empty and reads as `""` |
| `size()` | character count, terminator included |
| `~Crypter()` | runs `clear()`, so the end of the scope is always enough |

The site's blob in `EncryptedString` is never written to. The object seeds itself from it once, and `encrypt()` recomputes ciphertext from the object's own buffer. Reads and state changes are `const`-callable because the buffer and state flag are `mutable`, so an object passed as `const&` still reads. This also means one object is not thread safe, since two threads reading it race on the decode.

#### How this differs from skCrypter

The same model, with three deliberate differences:

- **The lifetime is C++'s.** skCrypter has no destructor, so its plaintext stays in the object until someone calls `encrypt()` or `clear()`. Here the destructor clears the buffer, and `clear()` drops the text early rather than tidying up at the end of every scope.
- **`get()` decodes.** skCrypter's `get()` returns the raw buffer, which still holds ciphertext until the decrypting accessor runs. Here every read accessor returns text, only `const` pointers come out, and no accessor returns ciphertext.
- **The state is a flag, not a sentinel.** skCrypter infers the encrypted state from the NUL terminator. The transforms here leave no recognisable sentinel to test, so the state is tracked explicitly. `clear()` is therefore final, and a cleared object is not re-encrypted into keystream bytes the way `skCrypter::encrypt()` would re-encrypt its zeroed buffer.

### 4. Required compiler flags

The library uses `if constexpr` and guaranteed copy elision, so C++17 is required:

- **MSVC and Visual Studio:** `/std:c++17`
- **GCC and Clang:** `-std=c++17`

For maximum stealth, use Release optimizations (`/O2`, `/Ob2` on MSVC). The per-site loop inlines into the calling code where the optimizer wants it. The short copy of the ciphertext that keeps the decode un-foldable is deliberately not inlined. See [What this does and does not buy you](#what-this-does-and-does-not-buy-you).

## Configuration macros

| Macro | Default | Effect |
| --- | --- | --- |
| `CRYPTER_BUILD_SALT` | `0u` | 32-bit value mixed into every site hash, and therefore into the seed and all four dimension selections. `0` keeps builds reproducible. The CMake option `DYNAMICCRYPTER_BUILD_SALT` generates a random value per build. |
| `CRYPTER_FORCEINLINE` | `__forceinline` on MSVC, `inline __attribute__((always_inline))` on GCC and Clang, `inline` elsewhere | Override the always-inline hint. Define it before including the header. |
| `CRYPTER_NOINLINE` | `__declspec(noinline)` on MSVC, `__attribute__((noinline))` on GCC and Clang, nothing elsewhere | Boundary around the one copy that keeps the decode un-foldable. Define it to nothing to let that copy inline: slightly faster and slightly weaker against whole-program constant propagation. |
| `CRYPTER_NO_STANDARD_CHECK` | undefined | Suppress the C++17 check. Not recommended. |
| `CRYPTER_USE_HW_CRC32` | undefined | Compatibility no-op. Defining it emits a `#pragma message`. CRC-32C is always available as the portable `Keygen::crc32c` generator. |

## The four dimensions

Every flavour combines one value from each row.

### Keystream generator

The keystream generator produces each per-character key.

| Value | Construction |
| --- | --- |
| `seed_xor` | `seed ^ index`, truncated to the character width |
| `lcg` | linear congruential stream (1664525 / 1013904223) |
| `xorshift` | xorshift32 stream |
| `splitmix` | splitmix-style add-multiply-mix stream |
| `crc32c` | CRC-32C over the index bytes |
| `mul_high` | multiply-and-take-the-high-bits stream |
| `murmur` | murmur3-style finaliser over seed and index |
| `rev_counter` | byte-reversed counter |

The keystream is materialised into a temporary array before the mode runs, which is what makes the four dimensions composable. The generators are pure functions of the seed and the index, so the inverse always sees the same sequence.

### Combiner

The combiner combines one character with one key.

| Value | Construction | Algebraically |
| --- | --- | --- |
| `bit_xor` | `value ^ key` | linear |
| `not_xor` | complement, then XOR key | affine |
| `bitrev` | reverse the bits, then XOR key | linear |
| `nibble_swap` | swap the nibbles of every byte, then XOR key | linear |
| `feistel` | one Feistel-lite round over the two halves | affine |
| `rotl_add` | rotate left by `key % 8`, then add key | non-linear (carries) |
| `add`, `sub` | add or subtract the key | non-linear (carries) |
| `mul_odd` | multiply by the odd part of the key, invertible mod 2ⁿ | non-linear |
| `sbox` | GF(2⁸) inverse composed with an invertible affine map (AES-style S-box) | non-linear |

The first five rows provide code-shape diversity, not algebraic strength. A solver that handles linear maps handles all of them. If your threat model includes algebraic key recovery rather than pattern matching, `sbox`, `mul_odd`, `add`, `sub`, and `rotl_add` are the ones that matter.

The S-box and its inverse are derived rather than written out by hand. The inverse comes from a walk of the multiplicative group of GF(2⁸), and the inverse S-box is built by inverting the permutation, so the pair agrees by construction. A `static_assert` proves it is a bijection on all 256 inputs at compile time.

### Mode

The mode controls how characters influence each other.

| Value | Construction |
| --- | --- |
| `stream` | each character is independent: `c[i] = C(p[i], k[i])` |
| `cbc` | `c[i] = C(p[i] ^ c[i-1], k[i])` |
| `cfb` | `c[i] = C(p[i], k[i] ^ c[i-1])`, so the keystream depends on the data |

`cbc` and `cfb` make the keystream a function of the ciphertext rather than the index alone, so there is no separable key schedule to lift out of the binary. Both are inverted by reading the ciphertext of the preceding step, which is why the inverse walks the processing order backwards. That walk also lets the inverse work in place, as the object's own `decrypt()` does: a descending walk reads the slot it needs before the step that overwrites it runs. Decoding out of place, as a `Crypter` does when it seeds itself from its site, reads the same untouched buffer.

PCBC is deliberately absent because its inverse needs the previous plaintext, and the backward walk over ciphertext does not have it. `cfb` provides the same data-dependent keystream without that cost.

### Order

The order sets the sequence in which characters are processed.

| Value | Sequence of indices |
| --- | --- |
| `forward` | `0, 1, 2, ...` |
| `backward` | `..., 2, 1, 0` |
| `rotate` | wrapped by a seed-derived offset |
| `evens_first` | `0, 2, 4, ..., 1, 3, ...` |
| `odds_first` | `1, 3, ..., 0, 2, ...` |

Chaining modes follow the processing order, so an unusual order changes the dependency graph as well as the loop shape.

## Classic presets

The eight classic flavours, expressed in the dimension scheme, are available as `DynamicCrypter::Presets::classic_N`:

| Preset | Dimensions |
| --- | --- |
| `classic_0` | `seed_xor` / `bit_xor` / `stream` / `forward` |
| `classic_1` | `seed_xor` / `rotl_add` / `stream` / `forward` |
| `classic_2` | `seed_xor` / `mul_odd` / `stream` / `forward` |
| `classic_3` | `seed_xor` / `bit_xor` / `cbc` / `forward` |
| `classic_4` | `seed_xor` / `not_xor` / `stream` / `forward` |
| `classic_5` | `crc32c` / `bit_xor` / `stream` / `forward` |
| `classic_6` | `seed_xor` / `feistel` / `stream` / `forward` |
| `classic_7` | `lcg` / `bit_xor` / `stream` / `forward` |

You can also select a flavour explicitly:

```cpp
using MyFlavour = DynamicCrypter::Flavour<DynamicCrypter::Keygen::splitmix,
                                         DynamicCrypter::Combiner::sbox,
                                         DynamicCrypter::Mode::cfb,
                                         DynamicCrypter::Order::odds_first>;

const DynamicCrypter::EncryptedString<char, 11, MyFlavour, 0x12345678u> site("Top Secret");
const DynamicCrypter::Crypter<char, 11, MyFlavour, 0x12345678u> secret(site);

std::cout << secret.get();   // reads decode; the site stays ciphertext
secret.encrypt();            // hide it again, then secret.clear() to drop it
```

## Per-build salt

Without a salt, keys are a pure function of the source. An analyst can recompute them from the preprocessed file, and two builds of the same source produce identical blobs, so one signature covers every binary you ship.

```sh
cmake -S . -B build -DDYNAMICCRYPTER_BUILD_SALT=ON
```

The option generates a random 32-bit value, stores it in the CMake cache so reconfiguring does not roll a new value and incremental builds stay stable, and defines `CRYPTER_BUILD_SALT`. Set `DYNAMICCRYPTER_SALT_VALUE` to control or reproduce the value, or clear the cache to roll a new one.

## What this does and does not buy you

**It raises:** the cost of bulk static extraction and signature matching. Every site has a different algorithm and key. With the salt, every binary does too. A YARA rule or byte-pattern scanner written for one sample matches nothing else, and static key recovery needs the salt. The site's encrypted bytes are also a compile-time constant in read-only memory, so a decode cannot rewrite them. The writable buffer that holds plaintext is always the object's own, never the site.

**It does not stop:** a human with a debugger. Plaintext must exist in memory at every use, so a breakpoint on whatever consumes the string (`WriteFile`, `send`, `MessageBox`) reads it directly. An emulator such as Unicorn or Triton can execute the decryption function and dump the result. No amount of per-site algorithm diversity changes that.

**The wipe is best effort.** `clear()` and the destructor zero the object's buffer through a `volatile` view, which stops an optimizer from deleting the stores as dead code. By then the characters may also sit in a register, in a `std::string` the caller built, or in a buffer the C library owns. The wipe narrows the window. It does not close it.

**Constant folding is blocked on purpose.** Because the ciphertext is a compile-time constant and the transform is a pure constant expression, a release optimizer could evaluate a whole decode at compile time and emit the plaintext into the image as data. That would defeat the library in the builds that matter. Every runtime decode therefore reads the ciphertext through a `volatile` view first (`detail::copy_opaque`) and only then runs the transform. A volatile access is the one kind of load a conforming compiler may not delete, reorder, or replace with a value it already knows, so the plaintext becomes an opaque run-time value and nothing downstream can be folded either. `encrypt()` and `decrypt()` only move values that came through that copy. `CRYPTER_NOINLINE` adds a function boundary on top, so even a whole-program optimizer cannot push the site's bytes into the decode.

Check this on your own build with a disassembler. The runtime result is invisible, and a compiler is always free to be smarter than expected. In a Release build of this repository at `/O2` with MSVC 19.44, the decode loads bytes one at a time from the read-only blob (`movzx eax, BYTE PTR [rdx+rcx]`), and no plaintext literal appears in the binary.

The cost is one extra copy of `size()` characters on the stack per decode, in addition to the object's buffer. The copy is a real function call rather than inlined code. Those are the knobs behind `CRYPTER_NOINLINE`. This does not change the limit above: an emulator or a debugger still reads plaintext from memory at use, because x86-64 and ARM64 both need the string in memory to consume it.

## Tests and example

```sh
cmake -S . -B build
cmake --build build
ctest --test-dir build --output-on-failure
```

Two targets are built:

| Target | Source | Purpose |
| --- | --- | --- |
| `DynamicCrypterTest` | `test/test.cpp` | Self-verifying test driver; exits non-zero if anything fails. |
| `DynamicCrypterExample` | `test/main.cpp` | Short consumer-facing usage example; built with the tests so it cannot rot, and smoke-run by `ctest`. |

Build options:

| Option | Default | Effect |
| --- | --- | --- |
| `DYNAMICCRYPTER_BUILD_SALT` | `OFF` | Generate a random per-build salt and define `CRYPTER_BUILD_SALT`. |
| `DYNAMICCRYPTER_SALT_VALUE` | empty | Use a specific hex salt without the `0x` prefix instead of generating one. The value is stored in the cache so incremental builds stay stable. |
| `DYNAMICCRYPTER_CXX_STANDARD` | `17` | Language standard for the tests and the example. The library needs at least 17, and the CI matrix uses this option to check that newer standards keep working. |
| `DYNAMICCRYPTER_WERROR` | `OFF` | Add `/WX` on MSVC or `-Werror` on GCC and Clang to the test and example targets. CI enables it for two jobs. |

The test target contains compile-time proofs and run-time checks:

- one `static_assert` per flavour being checked, so a failure names the exact dimensions that broke, and each is a separate constant evaluation because MSVC budgets those per expression;
- a full cycle for every value of every dimension, the eight presets on a long string, four seeds including both edge values, and all four character types: encrypt, decode into a buffer of its own, confirm the ciphertext survived the decode, then re-encrypt and compare against the original ciphertext;
- a spread of 12 sampled points across the 1200-combination product space, because the dimensions must still compose when combined;
- a check that over 256 sites the automatic selection reaches every value of every dimension, so a degenerate slice cannot silently shrink the flavour space;
- run-time checks of the macro and its state machine: reads decode, `encrypt()` reports ciphertext and hides it, a read brings the text back, `clear()` ends it, and none of it touches the site; pointer lifetimes; repeated and overlapping use of one call site; and that different seeds produce different ciphertexts.

Whether an optimizer folds a decode is not observable at run time, so the `volatile` copy that blocks it has no unit test. Check it by disassembling a Release build. The expected shape is recorded under [What this does and does not buy you](#what-this-does-and-does-not-buy-you).

## License and attribution

This project is licensed under the [MIT License](LICENSE).

### Acknowledgements and development

- **Architectural concept.** Inspired by the compile-time string encryption layout of [skCrypter](https://github.com/skadro-official/skCrypter) (MIT License).
- **Implementation.** Collaboratively developed with Google's Gemini LLM (September 2026).
- **Portability, tests, and tooling.** Contributed by Reasonix, an AI coding agent.

## Disclaimer

This project is for educational analysis, authorized security research, software reverse-engineering mitigation, and digital asset protection. The authors assume no liability for unintended or unauthorized deployment.
