# The HXB binary format (version 1)

A reference for the bytes `hxb` reads and writes, distilled from the Haxe 5
compiler's `hxbReader.ml` / `hxbWriter.ml`. This is what the library implements;
you don't need it to *use* `hxb`.

## Archive

`haxe --hxb file.hxb` produces a **zip** (entries *stored*, i.e. uncompressed,
with a data-descriptor / general-purpose bit 3 set). Each entry is one module at
`<target>/<package…>/<Module>.hxb`, e.g. `js/haxe/ds/Vector.hxb`.
`hxb.HxbArchive` reads it via the zip central directory and also writes plain
stored zips the compiler can read back.

## Module container

```
"hxb"              3 bytes, magic
<version>          1 byte  (currently 1)
chunk*                     until and including EOM
```

Each chunk:

```
<name>             3 ASCII bytes (e.g. "STR")
<length>           i32, little-endian
<payload>          <length> bytes
```

On disk, chunks are sorted by the **declaration ordinal** below, so order is
fixed (absent chunks are skipped). `hxb` preserves this, making container
round-trips byte-exact.

| # | Kind | Meaning |
|---|------|---------|
| 0 | STR | string pool |
| 1 | DOC | documentation pool |
| 2 | MDF | module forward: path, file, anon & mono counts |
| 3 | MTF | module types forward (names, positions, params, field forwards) |
| 4 | IMP | imports |
| 5–8 | CLR ENR ABR TDR | class / enum / abstract / typedef references |
| 9–11 | OFR OFD OBD | anonymous-object field refs / field defs / object defs |
| 12–15 | CLD END ABD TDD | class / enum / abstract / typedef definitions |
| 16 | EOT | end of module types |
| 17–18 | EFR CFR | enum-field / class-field references |
| 19–21 | CFD EFD AFD | class / enum / abstract field definitions |
| 22 | EOF | end of fields |
| 23 | EXD | deferred class-field expressions |
| 24 | EOM | end of module |

## Primitives

| Reader | Encoding |
|--------|----------|
| byte | unsigned 8-bit |
| bool | one byte, non-zero = true |
| i32 | 4 bytes little-endian, signed |
| i64 | low i32 then high i32 (little-endian) |
| f64 | the little-endian bits of an `Int64` (IEEE-754) |
| uleb128 | unsigned LEB128 (lengths, pool indices, references) |
| leb128 | signed LEB128 (source positions) |
| string | `uleb128` index into the string pool |
| raw string | `uleb128` byte length + UTF-8 bytes (used by the pools) |

Compounds: a **list** is a `uleb128` count followed by that many items; an
**option** is one byte (`0` = none, else a value follows).

- **path** = list(string) package + string name.
- **full path** = list(string) package + string module + string type.
- **pos** = string(file) + leb128(min) + leb128(max).
- **pos pair** = string(file) + leb128(min1) + leb128(max1) + leb128(min2) +
  leb128(max2); the second position is `{min1+min2, min1+max2}`.
- Inside typed expressions, positions are delta-encoded relative to a running
  position with a 1-byte selector (0 unchanged, 1 min, 2 max, 3 both, 4 full).

## Type instances, expressions, typed expressions

Type instances, the untyped AST and the typed AST are encoded as a leading tag
byte selecting a variant, followed by that variant's fields. The tag tables
(e.g. typed-expr `TBlock` has compact tags 30–39, `TCall` 70–79, binops
160–219) are implemented in `hxb.read.ModuleDecoder` and mirrored in
`hxb.write.ModuleEncoder`. `hxb` decodes every form the compiler emits; when
writing from the structured model it uses the simplest valid form of each.

## String pool

The string pool (`STR`) and doc pool (`DOC`) are written *last* during
serialization (they accumulate as content is written) but, being ordinals 0 and
1, are emitted *first*. The reader loads them up front so every later `string`
reference resolves by index.
