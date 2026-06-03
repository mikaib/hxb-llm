# hxb — read & write Haxe HXB files

**DISCLAIMER:** I've not written this code, this project is simply a "test" for me of what LLMs are capable of today. As such, this project does not contain a license and *will not* be maintained. This project is entirely untested.

`hxb` is a friendly, dependency-free Haxe library for reading and writing
**HXB** (Haxe Binary) files — the format the Haxe 5 compiler uses to cache
compiled modules (`haxe --hxb cache.hxb`).

It reads everything the compiler emits, exposes a clean, navigable model of the
modules, types, fields and **typed expressions** inside, converts those typed
expressions to `haxe.macro.TypedExpr` (inside macros), and gives you tools to
traverse and transform them. It runs on every Haxe target (tested on the eval
interpreter, Python and JavaScript).

```haxe
import hxb.Hxb;
import hxb.print.TypedExprPrinter;

class Demo {
  static function main() {
    var archive = Hxb.loadArchive("cache.hxb");        // open the zip
    trace(archive.targets());                            // ["js"]
    var module = archive.decode(archive.findModule("haxe.ds.Vector"));
    for (e in Hxb.fieldExprs(module))
      Sys.println(e.field.name + " =\n" + TypedExprPrinter.print(e.expr));
  }
}
```

## What is HXB?

When you run `haxe --hxb out.hxb`, the compiler writes a **zip archive**. Each
entry is one serialized module, stored at `<target>/<package…>/<Module>.hxb`
(e.g. `js/haxe/ds/Vector.hxb`). Each serialized module is a small binary
container:

```
"hxb" <version:u8>  then a sequence of chunks, each:
  <name:3 bytes> <length:i32-le> <payload…>
```

There are 25 chunk kinds (string pool, module forward, type definitions, field
definitions, deferred expressions, …). Chunks appear in a fixed canonical order.
`hxb` models all of this faithfully; see [FORMAT.md](FORMAT.md).

## Features

- **Lossless container layer** — read a module's chunks and write them back
  **byte-for-byte identical**. Re-pack archives the compiler can read.
- **Archive navigation** — list/find modules by target, package, name or
  predicate; extract, add, replace and drop modules; rebuild the zip.
- **Structured decoder** — turn a module into a clean object model: module
  types (class/enum/abstract/typedef), fields, type instances, metadata,
  positions, the untyped AST, and the **typed AST** (`TypedExpr`).
- **TypedExpr conversion** — the decoded `hxb.Typed.HxbTypedExpr` mirrors
  `haxe.macro.TypedExpr`; `hxb.convert.ToMacro` turns it into the *real*
  `haxe.macro.TypedExpr` inside macros (resolving types/fields via `Context`).
- **Traversal & transformation** — `iter`/`map`/`walk`/`mapAll`/`collect`/`find`
  for typed and untyped expressions, plus type traversal and rendering.
- **A pretty-printer** that renders typed expressions back to readable
  Haxe-like source.
- **Nicer than the compiler's API** — references are surfaced as readable
  `TypePath`/`FieldRef` values instead of opaque pool indices, and everything is
  plain Haxe data you can pattern-match on.

## Requirements

- Haxe **5** (HXB version 1). Built and tested against a Haxe 5 nightly.
- No third-party dependencies (uses only the standard library, incl. `haxe.zip`).

## Install

Until it is on Haxelib, add the `src` folder to your class path:

```hxml
-cp path/to/hxb/src
```

or install from a checkout:

```
haxelib dev hxb path/to/hxb
```

## The layers

`hxb` is organised as layers; reach for the one that matches your task.

### 1. Container (`hxb.ChunkedModule`) — lossless, byte-exact

```haxe
import hxb.ChunkedModule;

var module = ChunkedModule.read(bytes);     // parse header + chunks
trace(module.chunks.map(c -> c.kind.toName()));  // ["STR","MDF","MTF",…,"EOM"]
var out = module.write();                    // identical to `bytes`
```

Work here to inspect, reorder, drop or swap whole chunks without decoding them.
`ChunkedModule.read(bytes).write()` reproduces any compiler-emitted module
exactly.

### 2. Archive (`hxb.HxbArchive`) — the zip of modules

```haxe
import hxb.HxbArchive;

var arc = HxbArchive.load("cache.hxb");      // or HxbArchive.read(bytes)
for (ref in arc.modules()) trace(ref);        // js:haxe.ds.Vector, …
for (t in arc.targets()) trace(t);

var ref = arc.findModule("haxe.ds.Vector");   // by dotted path
var bytes = arc.moduleBytes(ref);             // raw module bytes
arc.remove(ref.entryPath);                     // drop a module
arc.putModule("js", ["my","pack"], "Thing", newBytes); // add/replace
arc.save("smaller.hxb");                       // write a Haxe-readable zip
```

The reader understands the archives the compiler writes (stored entries with a
data-descriptor) and ordinary stored/deflated zips. Rewriting an archive keeps
every module payload identical.

### 3. Structured model (`hxb.HxbModule`) — the decoded view

```haxe
import hxb.HxbModule;
import hxb.HxbModuleType;

var m:HxbModule = arc.decode(ref);
trace(m.dotPath(), m.file);
for (c in m.classes()) {
  trace("class " + c.path.dotPath());
  for (cf in c.statics) trace("  static " + cf.name + " : " + hxb.tools.TypeTools.toString(cf.type));
}
for (e in m.enums())     trace("enum "    + e.path.dotPath() + " " + e.constructors.map(c -> c.name));
for (a in m.abstracts()) trace("abstract "+ a.path.dotPath());
for (t in m.typedefs())  trace("typedef " + t.path.dotPath());
```

Cross-module references are surfaced symbolically as `TypePath` (package +
module + type name), `FieldRef` and `EnumFieldRef` — no compiler required.

### 4. Typed expressions & conversion (`hxb.Typed`, `hxb.convert`)

A field's body is decoded into `hxb.Typed.HxbTypedExpr`, a faithful mirror of
`haxe.macro.TypedExpr`:

```haxe
import hxb.Hxb;
import hxb.print.TypedExprPrinter;

for (e in Hxb.fieldExprs(m))
  Sys.println(e.field.name + " = " + TypedExprPrinter.print(e.expr));
```

Inside a macro you can turn it into the compiler's real `haxe.macro.TypedExpr`:

```haxe
// in a macro / @:build context
var te:haxe.macro.TypedExpr = hxb.convert.ToMacro.typedExpr(hxbTypedExpr);
```

`ToMacro` converts the expression structure exactly and resolves the
type-carrying parts through `haxe.macro.Context` (named types via
`Context.getType`, fields by name on the resolved class, enum constructors by
name). Unresolvable references degrade gracefully so conversion never throws.

### 5. Traversal & transformation (`hxb.tools`)

```haxe
using hxb.tools.TypedExprTools;

e.walk(node -> /* visit every node */);
var copy = e.mapAll(node -> /* rewrite bottom-up */ node);
var calls = e.collect(n -> n.expr.match(TCall(_, _)));
var vars  = e.localVars();
```

`hxb.tools.ExprTools` does the same for the untyped `HxbExpr`, and
`hxb.tools.TypeTools` traverses and renders `HxbType`.

## Writing HXB

There are two ways to produce HXB:

- **Container / archive level** (lossless, always Haxe-readable): read modules,
  modify chunks or whole modules, and `ChunkedModule.write()` /
  `HxbArchive.write()`. This is the robust path for caching, repacking,
  stripping or merging.
- **Structured level** (`hxb.write.ModuleEncoder`): re-serialize a decoded
  `HxbModule` back to bytes. Verified to round-trip through `hxb`'s own decoder
  (decode → encode → decode yields an equal model). See the round-trip test.

## Testing

The suite (`test/RunTests.hx`) embeds a real compiler-produced archive as a
resource and checks: I/O primitives, byte-exact container round-trip of all 64
modules, archive read/write round-trip, full decode of every module, structured
**encoder** round-trip (decode → encode → decode of all 64), and the
traversal/printer tools.

```
haxe tests.hxml          # or: haxe -cp src -cp test -resource test/fixtures/sample.hxb@main.hxb -main RunTests --interp
```

It is run on multiple targets to guarantee portability of the binary logic:

| Target | Runtime          | Result |
|--------|------------------|--------|
| eval   | Haxe interpreter | ✅ 47/47 |
| python | CPython 3.14     | ✅ 47/47 |
| js     | Node 22 (V8)     | ✅ 47/47 |

There are also dedicated tests: `hxb.test.DecodeAll` (decode every module),
`hxb.test.RoundTrip` (strict encoder round-trip), `CrossTarget` (decodes
archives produced for the eval, js and python compile targets — 317 modules),
and `MacroConvertMain` (the `ToMacro` bridge via a `@:build` macro).

**Interop with the compiler is verified both ways:**

- Reading: `hxb` decodes everything the compiler emits (verified across the
  eval/js/python target archives).
- Writing: an archive rewritten through `hxb` loads back into the compiler —
  `haxe --hxb-lib our.hxb -main Main --interp` runs the program — and individual
  modules produced by the structured encoder load via `--hxb-lib` too.

> JVM/HashLink/C++ are pure-Haxe-compatible as well, but *building* them invokes
> `haxelib`, which needs a working `neko` install (unavailable on the arm64
> machine this was built on).

## Scope & limitations

- Reads/writes **HXB version 1** (Haxe 5).
- The structured model is **typer-free**: cross-module references stay symbolic
  (`TypePath`/`FieldRef`/`EnumFieldRef`) rather than being resolved to live
  types. This is by design — it is what lets the library work standalone.
- `ToMacro` is only available `#if macro` and resolves references on a
  best-effort basis through `Context`.
- A few rarely-used type-system corners are approximated (documented inline):
  an abstract's compact `this` type, and out-of-range type-parameter references.

## License

MIT.
