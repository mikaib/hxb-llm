# Samples

Runnable examples. Run them on the eval interpreter (or any sys target) from
this `samples/` directory, with a Haxe 5 install on your `PATH`.

The default archive path in each sample is `../_fixtures/main.hxb` (the
checked-in fixture). Pass your own as the first argument.

### List an archive's modules

```
haxe -cp ../src -cp . -main ListArchive --interp
```

### Dump a module (types, fields, pretty-printed typed bodies)

```
haxe -cp ../src -cp . -main DumpModule --interp
```

Decodes `pack.Helper` by default and prints, e.g.:

```
class pack.Helper
  static suffix : (i:Int) -> String
      function(i) {
      	return " #" + i;
      }
```

### Strip an archive down to a package (manipulate + write)

```
haxe -cp ../src -cp . -main StripArchive --interp
```

Keeps only modules under the `pack` package and writes `stripped.hxb`, then
re-opens it to prove it is valid.

> Tip: to point a sample at your own cache, edit the default paths at the top of
> each sample's `main()` — argument passing to `--interp` varies by setup.
