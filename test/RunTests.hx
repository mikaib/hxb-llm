import haxe.io.Bytes;
import hxb.*;
import hxb.io.ByteReader;
import hxb.io.ByteWriter;
import hxb.tools.TypedExprTools;
import hxb.tools.TypeTools;
import hxb.print.TypedExprPrinter;

using hxb.tools.TypedExprTools;

/**
	The portable unit-test suite. Loads the fixture archive from an embedded
	resource (`-resource ../_fixtures/main.hxb@main.hxb`) so it runs identically
	on every target (eval, js, python, jvm, hl, cpp, …).

	Build/run, e.g.:
	  haxe -cp src -cp test -resource ../_fixtures/main.hxb@main.hxb -main RunTests --interp
**/
class RunTests {
	static var checks = 0;
	static var failures = 0;

	static function ok(name:String, cond:Bool) {
		checks++;
		if (!cond) {
			failures++;
			Log.println("  FAIL " + name);
		}
	}

	static function section(s:String)
		Log.println("\n== " + s + " ==");

	static function bytesEqual(a:Bytes, b:Bytes):Bool
		return a.length == b.length && a.compare(b) == 0;

	/** A canonical structural string used to compare decoded models. **/
	static function canonical(m:HxbModule):String {
		final b = new StringBuf();
		b.add(m.dotPath() + "|" + m.file + "\n");
		for (t in m.types)
			b.add(Std.string(t) + "\n");
		for (e in Hxb.fieldExprs(m))
			b.add(e.field.name + ":" + TypeTools.toString(e.field.type) + "=" + TypedExprPrinter.print(e.expr) + "\n");
		return b.toString();
	}

	static function main() {
		final zip = haxe.Resource.getBytes("main.hxb");
		if (zip == null) {
			Log.println("FATAL: fixture resource 'main.hxb' not embedded");
			Log.exit(2);
		}

		// --- primitives -----------------------------------------------------
		section("io primitives");
		for (v in [0, 1, 127, 128, 300, 16384, 1 << 20, 0x3FFFFFF]) {
			final w = new ByteWriter();
			w.writeUleb128(v);
			ok('uleb $v', new ByteReader(w.getBytes()).readUleb128() == v);
		}
		for (v in [0, 1, -1, 63, 64, -64, -65, 8192, -8192, 1 << 20, -(1 << 20)]) {
			final w = new ByteWriter();
			w.writeLeb128(v);
			ok('leb $v', new ByteReader(w.getBytes()).readLeb128() == v);
		}
		for (v in [0, -1, 2147483647, -2147483648, 123456]) {
			final w = new ByteWriter();
			w.writeInt32(v);
			ok('i32 $v', new ByteReader(w.getBytes()).readInt32() == v);
		}
		for (f in [0.0, 1.5, -3.25, 1e308, 3.141592653589793]) {
			final w = new ByteWriter();
			w.writeDouble(f);
			ok('f64 $f', new ByteReader(w.getBytes()).readDouble() == f);
		}
		{
			final w = new ByteWriter();
			w.writeRawString("héllo 世界");
			ok("utf8", new ByteReader(w.getBytes()).readRawString() == "héllo 世界");
		}

		// --- archive --------------------------------------------------------
		section("archive read + navigation");
		final arc = HxbArchive.read(zip);
		ok("64 modules", arc.count() == 64);
		ok("one target (eval)", arc.targets().length == 1 && arc.targets()[0] == "eval");
		ok("find pack.Helper", arc.findModule("pack.Helper") != null);
		ok("find by name Array", arc.findByName("Array").length == 1);

		// --- archive write round-trip --------------------------------------
		section("archive write round-trip");
		final rewritten = HxbArchive.read(arc.write());
		ok("same module count after rewrite", rewritten.count() == arc.count());
		var sameBytes = true;
		for (path in arc.entries())
			if (!bytesEqual(arc.getBytes(path), rewritten.getBytes(path))) {
				sameBytes = false;
				Log.println("    differs: " + path);
			}
		ok("all module payloads identical after archive rewrite", sameBytes);

		// --- container byte-exact round-trip (every module) -----------------
		section("container byte-exact round-trip (all 64)");
		var allRound = true;
		for (path in arc.entries()) {
			final orig = arc.getBytes(path);
			final out = ChunkedModule.read(orig).write();
			if (!bytesEqual(orig, out)) {
				allRound = false;
				Log.println("    not byte-exact: " + path);
			}
		}
		ok("every module round-trips byte-for-byte", allRound);

		// --- decode every module --------------------------------------------
		section("decode all modules");
		var decoded = 0, texprNodes = 0, types = 0, fields = 0;
		for (ref in arc.modules()) {
			final m = arc.decode(ref);
			decoded++;
			types += m.types.length;
			for (e in Hxb.fieldExprs(m)) {
				fields++;
				texprNodes += e.expr.count();
			}
		}
		ok("decoded all 64", decoded == 64);
		ok("decoded many types", types > 100);
		ok("decoded many field exprs", fields > 100);
		ok("walked many texpr nodes", texprNodes > 1000);
		Log.println('   (types=$types fieldExprs=$fields texprNodes=$texprNodes)');

		// --- structured encoder round-trip ---------------------------------
		section("structured encoder round-trip (all 64)");
		var encOk = true;
		for (ref in arc.modules()) {
			final m1 = arc.decode(ref);
			final m2 = Hxb.decodeModule(Hxb.encodeModule(m1));
			if (canonical(m1) != canonical(m2)) {
				encOk = false;
				Log.println("    encode round-trip differs: " + ref);
			}
		}
		ok("every module re-encodes + re-decodes to an equal model", encOk);

		// --- tools ----------------------------------------------------------
		section("tools + printer");
		final helper = arc.decode(arc.findModule("pack.Helper"));
		var printedSuffix = false;
		for (e in Hxb.fieldExprs(helper))
			if (e.field.name == "suffix") {
				final src = TypedExprPrinter.print(e.expr);
				ok("printer non-empty", src.length > 0);
				ok("printer shows concat", src.indexOf("+") >= 0);
				ok("mapAll identity preserves node count", TypedExprTools.mapAll(e.expr, x -> x).count() == e.expr.count());
				printedSuffix = true;
			}
		ok("found suffix()", printedSuffix);
		ok("TypeTools renders fun type", TypeTools.toString(TFun([{name: "i", opt: false, t: TInt}], TString)) == "(i:Int) -> String");

		// --- summary --------------------------------------------------------
		Log.println('\n$checks checks, $failures failures');
		if (failures > 0)
			Log.exit(1);
		Log.println("ALL TESTS PASSED");
	}
}
